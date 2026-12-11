# AL review evaluation

The evaluation is convention-driven. The harness discovers every `<layer>/skills/review/al-<domain>-review.md` leaf across the enabled `microsoft`, `community`, and `custom` layers. Duplicate domains resolve with `custom > community > microsoft` precedence. For each selected leaf, the harness finds paired knowledge across the same layers, applies the same precedence to duplicate article slugs, selects the first article (by filename) with both `.bad.al` and `.good.al` companions, and derives the expected positive and clean control automatically. Adding a conforming leaf requires no scoring-contract edit.

`review-fixtures.json` retains global thresholds, waivers, comment handling,
domain-wide contexts and legacy selections. Its overrides may specify either
`article` or an ordered `articles` array, not both. Do not reorder existing
selections: the first article retains the stable `<domain>-bad` and
`<domain>-good` manifest IDs; additional articles use slug-qualified IDs.

For a new paired article, add **one article-local registration** at
`evaluation/articles/<domain>/<article-slug>.json`. Use `{}` to select the
pair, or supply `context` and optional `cleanContexts` as described below.
Do not also add it to the central legacy list. Registrations append in ordinal
slug order after legacy selections; without an explicit legacy selection, the
convention-selected first pair remains the anchor. Two independent additions
then create different files rather than editing the same array/object boundary.

`tools/Read-ReviewFixtureManifest.ps1 -Root .` returns the effective configuration
used by the harness and context tests. An explicit `-ManifestPath` on either
the reader or harness remains a **complete snapshot** and does not load local
registrations. To save one:

```powershell
& .\tools\Read-ReviewFixtureManifest.ps1 -Root . |
    ConvertTo-Json -Depth 20 | Set-Content "$env:TEMP\review-fixtures-snapshot.json"
```

Registration paths must use lowercase hyphenated domain/article names.
Their JSON must be an object with only `context` and `cleanContexts`.
Duplicate JSON keys, duplicate legacy selections, conflicting legacy article
contexts, missing pairs, and invalid metadata fail explicitly. Keep evaluation
metadata here, not in knowledge frontmatter or production retrieval indexes.

CI also measures selected paired articles against every effective article that
has both AL companions. A changed paired article must be selected by the
domain convention or an override. When adding it would not provide a useful
deterministic regression, add a narrow `coverageWaivers` entry with its exact
article path and a non-empty reason. Waivers are reviewable exceptions, not a
substitute for domain coverage. The generated coverage report includes totals
and per-domain ratios; the ratio is informational, while changed-file coverage
is mandatory. A registration-only edit or deletion also checks its associated
effective pair, so removing registration cannot silently remove changed coverage.
Renames are collected as deletion plus addition, preserving both article paths.

On pull requests, changed paths are measured from the first parent of the
checked-out synthetic merge to that merge, so coverage uses the base actually
tested rather than a potentially stale event `base.sha`. Pushes retain the
event's before-to-after comparison (or last-commit fallback for an absent/zero
before SHA). The collector fails if a PR checkout is not a two-parent merge or
Git cannot resolve a requested comparison. Regression checks run in fixture CI
and can also be run with `pwsh .github/scripts/Test-ReviewChangedPaths.ps1`.

Model-facing preparation hashes case IDs, neutralizes `Good`/`Bad` object-name tokens, and removes full-line sample comments so neither the article slug, domain, nor expected outcome reveals the answer.

One kind of full-line comment is kept in every sample, the standalone BDD tag line: `//`, optional spaces or tabs, then one of the uppercase tags `[FEATURE]`, `[SCENARIO]`, `[GIVEN]`, `[WHEN]` or `[THEN]`, followed by a space, a tab or the end of the line. These tags are the evidence the testing articles read (`test-feature-scenario-tags`, `given-blocks-must-cover-full-precondition-chain`, `test-one-when-per-test`), so every selected testing sample with `[Test]` procedures carries them, except the untagged `test-feature-scenario-tags` positive. Other case or spelling (`[Given]`), longer tokens (`[WHENEVER]`), punctuation after the bracket (`[WHEN]:`), `///` comments and tags after code are not tag lines; inline comments after code are never removed. A kept tag line reaches the model, so it must describe the step neutrally and on one line: validation fails when a tag line in a selected sample contains `Good`, `Bad` or `anti-pattern`, checked before neutralization, and an explanation for human readers belongs in an ordinary comment line, which preparation removes. The patterns live in `tools/Review-FixtureText.ps1`.

When applicability depends on deployment facts that AL cannot establish, use
the article-local registration's non-empty `context` string. For example,
the existing workflow registration lives at
`articles/events/register-workflow-libraries-through-extension-points.json`.
Legacy `articleOverrides` within domain overrides remain supported.
Article-specific context replaces the domain-wide context for that positive and clean pair
and survives in all prepared request formats. Include all necessary deployment
facts, but no expected finding, article path, fix, or assessment of code quality.
Other selected articles retain their existing domain context, if any.

The registration can also supply `cleanContexts` alongside `context`, an object mapping lowercase
hyphenated control names to non-empty context strings. Each control reuses the
article's `.bad.al` source with that context and expects no findings. Its stable
manifest ID is `<domain>-<slug>-clean-<name>`; model-facing IDs remain opaque.
Use this only when changing the deployment prerequisite makes the same source
legitimate. The MCP description article supplies Business Central online 28 and
MCP exposure to both normal cases, then adds a REST-only, non-MCP clean context.
This controls applicability without treating every API lacking `AboutText` as
a defect. Invalid or unselected article overrides fail validation.

The context regression check runs the real preparer and scorer, verifies all
three request formats, context isolation, unchanged neutralization, mandatory
clean controls, and rejection of findings on the non-MCP input. It also checks
exact and near-miss BDD tag lines, that every prepared input minus its kept tag
lines equals the previous preparation, and that an outcome label in a tag line
fails validation:

```powershell
pwsh ./tools/Test-ReviewFixtureContexts.ps1 -Root .
```

The reporting Skip clarification is intentionally unpaired. Its former
`currreport-skip-does-not-stop-trigger-code` positive assumed that statements
after a direct `Skip()` ran in the same trigger; BC 28.4 evidence contradicts
that premise. Both obsolete companions and their override were retired, not
relabelled as a new defect. Negative knowledge remains available to reviewers
without inventing a positive for this paired-only harness. The separate Break
loop-control pair remains selected. No coverage waiver is needed for an
article without a pair.

The core AL samples for BLOB loading, isolated shipment events, expense-page
scope filters, and stream encoding include their minimal demo tables in each
companion independently. BLOB field types and shipment status members therefore
survive preparation without relying on another sample. The stream-encoding
clean control deliberately writes UTF-8 text and downloads the existing bytes
through a default-encoding InStream: transport alone does not transcode text
and must not trigger the encoding rule.

An article whose rule is about comments themselves cannot be evaluated once its samples lose their full-line comments. List it under `keepComments` in `review-fixtures.json` (an `article` path and a non-empty `reason`) and preparation keeps that article's sample comments; `Good`/`Bad` tokens are still neutralized. Use it only when the rule is about the comments, and prefer `coverageWaivers` when keeping them would reveal the expected outcome.

The SCM `articles` override deliberately selects every rule in the initial
functional domain, producing nine positive cases and nine clean controls.
Business context is executable: document/status `TestField` guards,
calculated-revaluation fields, source-transfer base quantities, warehouse
reconciliation steps, and additional-demand promising parameters survive
neutralization. Do not move those preconditions into comments or generic
"posting" helper names; removing them can turn a real defect into a valid
alternative workflow. The clean pairs exercise the supported APIs selected by
the same routing cues, not merely unrelated code that contains no SCM tokens.

The Finance override deliberately covers every paired Finance article, not
only the first filename. Its shared context supplies the target version and
localization but deliberately omits application area, as production callers
often do. Finance applicability must come from its source-surface gate, not
an artificial evaluation-only area hint. Scenario prerequisites live in
executable AL: the document-balance cases check the template setting, and the
VAT cases encode the imported net/VAT/gross totals and applicable VAT mode.
Do not move these prerequisites into comments that preparation removes.
Clean samples also retain supported operational edits, temporary ledger/set
buffers, legitimate entry-number APIs, and reads of individual shortcut
dimensions so these exceptions are exercised rather than blanket-excluded.

The testing license-failure pair supplies BC 29.2 deployment context only to
that article: the codeunit is newly introduced, purchase posting is licensed,
and direct insertion into the real posted header is not. Both companions
retain their fixture construction and retrieval after neutralization. The
clean companion visibly creates the vendor and invoice and sets the posting
date, consistent with the separate GIVEN-chain rule. The specific posted-write
cue owns that construction defect instead of emitting duplicate generic
fixture or missing-field findings. The pair exercises the introduced-fixture
branch of the rule; it does not prove
baseline-relative attribution from a standalone file, reproduce a tenant's
license checks, or establish that every SaaS identity has these rights.

The DataAccessIntent and hot-ledger related-table pairs are explicitly selected.
Their article-specific contexts supply BC 28; the latter also states that one
integration alone supplies and consumes the metadata, with no native ledger
list-column requirement. Those workload facts cannot be inferred from the
standalone table declarations after comments are stripped. The contexts reach
both positive and clean inputs without affecting other performance pairs.

## Validate the corpus

```powershell
pwsh ./tools/Test-ReviewFixtures.ps1 -Root .
```

This credential-free check proves every selected leaf maps to a same-named knowledge domain with at least one complete AL sample pair and that all configured overrides are valid.

To reproduce the changed-file gate and emit the same measurable report as CI:

```powershell
$head = git rev-parse HEAD
$base = git merge-base origin/main $head
& .\.github\scripts\Get-ReviewChangedPaths.ps1 -EventName push `
    -CommitSha $head -BaseSha $base -OutputPath "$env:TEMP\changed-paths.txt"
pwsh .\tools\Test-ReviewFixtures.ps1 -Root . `
    -ChangedPathsFile "$env:TEMP\changed-paths.txt" `
    -CoverageReportPath "$env:TEMP\review-coverage.json"
```

Run this after committing the changes. For an actual two-parent PR test merge,
use `-EventName pull_request` and its full SHA instead: the collector derives
the tested base from its first parent, not stale PR event metadata.

## Run a fast-model evaluation

1. Prepare neutral inputs:

   ```powershell
   pwsh ./tools/Test-ReviewFixtures.ps1 -Root . -PrepareDirectory ./.evaluation-run
   ```

   This is also the CI path. It derives all cases, builds the current index, requires the convention-selected article to rank naturally into the candidate cutoff, and prepares the neutral requests.

2. For a fast/small model, use one fresh invocation per `request-case-*.json`. Each request embeds the exact leaf instructions, that domain's candidate index rows with authoritative paths, and one opaque case. The model opens only matching articles and copies finding IDs from `candidateArticles[].path`. Save each response with the matching `result-case-*.json` name in the same directory.

  `request-<domain>.json` files provide optional leaf batches containing every selected case for that domain and identify the selected layer-owned skill path; save those as `result-<domain>.json`. A normal convention-selected domain has one bad/good pair, while an `articles` override contributes one pair per listed article plus any registered context controls. Directory scoring prefers `result-case-*.json` when present and otherwise falls back to `result-*.json`. `review-request.json` is an optional all-domains stress test for larger models. Neither batch form is the preferred fast-model profile.

3. Save only this result shape:

   ```json
   {
     "cases": [
       {
         "id": "case-a1b2c3d4",
         "findings": [
           { "id": "microsoft/knowledge/appsource/permission-sets-cover-setup-and-usage-without-super.md" }
         ]
       }
     ]
   }
   ```

   Include every case. A clean control has an empty `findings` array.

4. Score all per-leaf results together:

   ```powershell
   pwsh ./tools/Test-ReviewFixtures.ps1 -Root . -ResultsDirectory ./.evaluation-run
   ```

   For a single combined stress-test result, use `-ResultsPath` instead.

The committed gate requires full expected recall, the exact convention-derived article ID, and no findings on clean controls.

## Feature design evaluation (experimental)

[`feature-design-fixtures.json`](feature-design-fixtures.json) contains two
plain-language requests: a new maintenance-contract master entity and a
contracts API with background synchronization. Each fixture describes
outcomes a reviewer would expect, not a single prescribed design.

From the repository root, with Python and `jsonschema` installed, score a
saved report:

```shell
python tools/score_feature_design.py maintenance-contracts-new-entity evaluation/feature-design-examples/maintenance-contracts-new-entity.json
python tools/score_feature_design.py contracts-api-and-nightly-sync evaluation/feature-design-examples/contracts-api-and-nightly-sync.json
python tools/test_score_feature_design.py
```

The scorer checks the report schema, the existence and consistency of its
knowledge citations (including app dependencies), and each fixture's design
expectations. Object targets use canonical AL names, including parentheses
that are part of the name. The scorer exits with
status 1 when a check fails. The API report is a demonstration, not a blind
evaluation: the agent saw part of its fixture while searching. The current
skill explicitly excludes `evaluation/` from knowledge retrieval.

Each JSON report has a readable Markdown counterpart, rendered with
`tools/ConvertTo-FeatureDesignMarkdown.ps1 -ReportPath <report.json>` from the
BCQuality checkout that supplied its citations. The regression tests also
exercise the renderer when PowerShell is available.

## Measure knowledge discovery

The fixture gate above proves that a deterministic keyword ranker can reach
each selected article. Discovery measurement instead records what an agent
actually saw, opened and cited through READ's bounded retrieval, so a missed
article can be attributed to a stage. It is evaluation tooling: it does not
change Entry, READ, DO, any leaf, or the findings-report contract, and it adds
no ranking or omission to the catalog.

### Trace

Set `BCQUALITY_DISCOVERY_TRACE` to an absolute `.jsonl` path in the process
that runs one leaf or question. `Search-Knowledge.ps1` (catalog pages and
`-ListDomains` directory pages) and `Get-KnowledgeArticles.ps1` then append one
record per successful call, after building their unchanged output. Unset, no file is touched. An invalid or
unwritable path fails the call rather than silently losing records. Records
follow [`schemas/discovery-trace.schema.json`](../schemas/discovery-trace.schema.json)
and contain only relative BCQuality paths, applicability, request context,
counts, hashes and byte sizes: never article bodies, source code, absolute local
paths, exception text or timestamps. A call that fails after its parameters bind
appends one `failed` record with the exception type, a stable `errorCategory`,
and the requested domain or paths only when they are
canonical relative names (others are counted in `invalidDomain` or
`invalidRequested`), then fails as before with its full error. Traces still show which articles an
agent consulted for a private case, so keep run directories with the rest of
the private evaluation data. Catalog records carry
`domainKnown: false` when the requested domain is absent from the prepared index.
Native-file reads bypass the helpers; a host may append `native-read` records
(path, `via` tool, and `source`: `host-log` or `self-report`) from its own tool
logs so they appear in the trace. A citation without a traced body fails
acceptance and is excluded rather than guessed.

Use one trace file per invocation so concurrent leaves never share a file.

### Ground truth

- Review fixtures: `Test-ReviewFixtures.ps1 -CasesPath <private.json>` writes
  the derived cases with manifest and model IDs and expected articles. It
  refuses a path inside `-PrepareDirectory`; never show it to the model.
- Plain language: [`discovery/questions.json`](discovery/questions.json)
  holds 24 hand-written questions (16 single-domain design and knowledge
  questions across 8 domains, 4 cross-domain design questions, 4 gap
  controls). `expected` articles must be cited; `acceptable` articles may be
  cited without counting as false citations; gap questions should return
  `no-knowledge`. Write questions in the requester's vocabulary rather than
  copying article titles or keywords; the report shows the shared-term ratio.

### Offline baseline (no model)

```powershell
pwsh ./tools/Test-ReviewFixtures.ps1 -Root . -CasesPath "$env:TEMP\cases.json"
pwsh ./tools/Measure-KnowledgeDiscovery.ps1 -Root . -Offline `
    -CasesPath "$env:TEMP\cases.json" -OutputDirectory "$env:TEMP\discovery-offline"
```

For selected fixtures, every paired article in review-leaf domains and every
question, it reports catalog reachability (`technologies=al`, other dimensions
omitted) and CI ranker top-10 membership. It is an optimistic upper bound,
not agent behavior.

### Run layout and classification

A host prepares a frozen BCQuality copy without `evaluation/` or `.git`,
prepares its index once, and records one directory per invocation:

```text
<run>/run.json                      runId, bcqualityRoot, bcqualityCommit,
                                    sourceRoot, requested (model settings),
                                    observed and aiCredits (host evidence or null)
<run>/knowledge-index.json          the prepared index every invocation used
<run>/invocations/<name>/invocation.json
                                    kind (review|question), id (model case ID
                                    or question ID), sourcePaths (review),
                                    optional repeat (positive integer, for
                                    repeated questions or cases),
                                    optional contaminated/contaminationReason,
                                    optional usage {model, inputTokens,
                                    outputTokens, aiCredits, modelCalls,
                                    toolCalls, selfValidationCalls,
                                    wallSeconds} from the host
<run>/invocations/<name>/trace.jsonl   absent when no helper ran
<run>/invocations/<name>/response.json the raw, unchanged return
```

Keep reviewers blind to expected answers, keep fixture and knowledge revisions
frozen, record requested settings before dispatch, and classify only after
every invocation has finished:

```powershell
pwsh ./tools/Measure-KnowledgeDiscovery.ps1 -Root . -RunDirectory <run> `
    -CasesPath "$env:TEMP\cases.json"
```

Each output passes the existing acceptance gate first:
`Validate-FindingsReport.ps1` with the traced delivered paths as
`-RetrievedArticlePaths`, or `validate_knowledge_response.py` with
read evidence generated from the trace. Invalid, schema-invalid-trace and
contaminated invocations are listed and excluded from rates. Each expected
article of a valid positive case or question gets the first matching class:

| Class | Meaning |
| --- | --- |
| `cited` | cited in the validated output |
| `not-covered` | absent from the prepared index |
| `opened-not-cited` | complete body delivered, not cited |
| `not-delivered` | requested, but no complete body was delivered |
| `request-failed` | only requested by helper calls that failed |
| `not-selected` | returned in a catalog page, never requested |
| `filtered-by-applicability` | every catalog request for its domain was fully paged without it (reason `applicability (<request context>)`), or it was excluded by layer configuration (reason `configuration`) |
| `not-surfaced` | its domain was never searched, or a request for it stopped paging before it; the reason says when another complete request in a different context also omitted it (`ambiguous`), and names unknown domains searched and a native read of `knowledge-index.json` |

Clean controls report whether any article was cited; positives report
citations outside the expected set; gap questions count every citation as
false. `discovery-report.json` and `discovery-report.md` give per-domain
funnels (in catalog, requested, delivered, cited), miss classes, plain-language
results by kind (one item per question repeat), helper calls including failed
calls and domain-directory calls, native reads, catalog and body bytes,
estimated helper tokens (bytes / 4), host-reported tokens, AI credits, tool
calls, self-validation calls and wall time when the host supplied them,
invalid outputs grouped by their most specific validator error, and a list of
every miss with its invocation and repeat. Reports contain no timestamps and are deterministic.

```powershell
pwsh ./tools/Test-KnowledgeDiscovery.ps1 -Root .
```

checks every class, exclusion and the offline baseline without a model.
