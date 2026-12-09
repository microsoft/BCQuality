# Contributing to BCQuality

[Documentation](README.md) | [Knowledge by domain](using-bcquality.md#knowledge-by-domain) | [Authoring reference](../skills/write.md)

Partners are welcome to contribute shared knowledge, examples, skills, and
documentation. To report an incorrect finding without preparing a change,
use the [support guide](troubleshooting.md#reporting-a-problem).

## Your first contribution

You can propose shared guidance without write access to the upstream
repository. Use this path for a correction or a new article:

1. Search the [existing knowledge](using-bcquality.md#knowledge-by-domain) and
   [open issues](https://github.com/microsoft/BCQuality/issues). Correct or
   extend an existing article when it already owns the concern; add a new
   article only for a distinct concern that meets the admission test below.
2. [Fork BCQuality](https://github.com/microsoft/BCQuality/fork) into your GitHub
   account or organization, clone your fork, and create a working branch from
   the current upstream `main`. Make edits in that branch, not the plugin cache.
3. Choose the [owning layer and domain](#choose-the-right-destination), then
   edit the article or use the [shared-article starter](#shared-article-starter).
   A contribution intended for everyone does not belong in `custom/`.
4. Add supporting sources and relevant good/bad samples. For a false positive,
   explain the valid pattern and the mistaken finding the rule should prevent.
   Register a new pair in its own
   `evaluation/articles/<domain>/<article-slug>.json` file (`{}` selects it;
   add neutral deployment `context` only when needed), not a shared selection
   array. See [evaluation](../evaluation/README.md).
5. Run the [documented checks](#before-opening-a-pr), then commit and push
   your branch to your fork.
6. On GitHub, open a pull request with **base repository
   `microsoft/BCQuality`, base branch `main`**, and your fork's working branch
   as the head. Explain why the change is needed and respond to review by
   pushing further commits to the same branch.

Merged content is not automatically loaded into an existing agent session.
Consumers must pick up the updated content through their installation or
checkout; see [updates and versions](customizing-bcquality.md#updates-and-versions).

## What belongs here

BCQuality is a remedial knowledge base. A knowledge file exists because a
capable LLM **would get something wrong, or miss something, without it**, not
simply because the topic is important. Apply this admission test:

> If this file did not exist, would a modern LLM reviewing or generating BC
> code make a BC-specific mistake that the configured compiler, analyzers, and
> tests would not reliably catch, or would it misinterpret or incorrectly
> remediate one of their diagnostics?

Good candidates encode a BC-specific mechanic that models get wrong, a
version-dependent behavior, or a misleading interpretation of an analyzer
rule. For example:

- [SetLoadFields and filters can be called in either order](../microsoft/knowledge/performance/use-setloadfields-for-partial-records.md): their relative order does not change the projection. This prevents an incorrect performance finding.
- [Boolean page record triggers default to true](../microsoft/knowledge/error-handling/page-boolean-triggers-default-to-true.md): omitting an explicit `exit(true)` is not itself a defect.
- [Page fields can inherit captions](../microsoft/knowledge/style/caption-required-on-page-fields.md): an omitted page-level property is not sufficient evidence that a caption is missing.

Generic advice such as "use HTTPS," "do not hardcode secrets," or "keep
transactions short" does not earn a separate knowledge file merely by being
sound advice. Negative clarifications that prevent false positives are as
valuable as rules that catch defects.

Do not add knowledge whose anti-pattern is fully and deterministically detected
by the AL compiler or a standard analyzer. This applies to authoring as well as
review: an authoring agent should compile with the consuming app's actual
ruleset and correct the resulting diagnostics instead of carrying prose copies
of analyzer rules in context. Analyzer-related knowledge belongs here only when
it adds a BC-specific exception, version boundary, cross-object implication, or
remediation constraint that the diagnostic itself cannot establish. Merely
explaining why a deterministic rule exists is not sufficient.

**Skills hold discovery and execution mechanics; knowledge files hold BC
facts.** Correct or extend a knowledge article when a BC fact is missing or
wrong. Do not hide that fact in a skill's instructions. A genuine routing,
input, or output-contract problem belongs in the skill instead.

## Choose the right destination

| Change | Destination |
| --- | --- |
| Knowledge in a Microsoft-owned review domain | `microsoft/knowledge/<domain>/` |
| Knowledge accompanying a Community-owned skill | `community/knowledge/<domain>/` |
| Company-specific policy or an override | `custom/` in your own fork; never an upstream contribution |
| Partner instructions or how-to guidance | `docs/`, linked from the documentation index |

Layer ownership follows the skill and domain, **not your employer**. For
example, a partner's performance clarification belongs beside the Microsoft
performance skill's corpus. Do not use Community as a staging area for an
already Microsoft-owned domain. A split may exist briefly during promotion,
but the skill and its canonical corpus should move together.

Upstream automatically closes PRs adding custom content. Follow
[Customizing BCQuality](customizing-bcquality.md) for organization-only rules.
Do not introduce a new shared domain without the action skill that consumes
it and the matching evaluation samples.

## Author a knowledge article

Read [READ](../skills/read.md) for the schema and
[WRITE](../skills/write.md) for the authoring rules. Use an existing article
in the same domain as a starting point, then remove unrelated guidance.

Every article has six required frontmatter fields: `bc-version`, `domain`,
`keywords`, `technologies`, `countries`, and `application-area`.
`domain` must match its containing directory. Keep one concern per file,
ideally under 50 lines and no more than 100.

`Description` is required. Put recommendations in `Best Practice` and mistakes
to catch in `Anti Pattern`; those are the normative sections. Explain
legitimate exceptions so a reviewer does not turn a useful rule into a false
positive. Code fences are not allowed in knowledge articles.

### Shared-article starter

Use [caption-required-on-page-fields.md](../microsoft/knowledge/style/caption-required-on-page-fields.md)
as a complete shared-knowledge example. It demonstrates all six metadata
fields, a clear concern, normative guidance and exceptions, linked good/bad
samples, and authoritative sources.

For a new concern, follow that structure but choose your own descriptive
filename, domain, applicability, keywords, and guidance. Replace its sources
and sample links with ones supporting your concern; do not duplicate the
caption rule. If you are correcting caption guidance itself, edit the
existing article instead. Use a company-only rule only in your fork's Custom
layer, following the separate [customization example](customizing-bcquality.md#add-an-organization-specific-rule).

### Sources and examples

When adding or changing a platform claim, link the authoritative source that
supports it, preferably the specific Microsoft Learn API/property page or a
public source definition. State version constraints when they matter. Avoid
"upstream guidance says" without a link. If the source is unavailable or the
guidance is organization policy or empirical observation, say so explicitly
rather than presenting it as an official platform guarantee.

Place source links in a short `References` section or beside the relevant
claim. References do not replace the rule: keep all load-bearing guidance in
the normative sections. This adds traceability without adding frontmatter
fields or changing the schema.

Put demonstration code in sibling files:

```text
<slug>.md
<slug>.good.al
<slug>.bad.al
```

Reference each sample with a clickable link whose label retains the filename,
for example `` [`<slug>.good.al`](<slug>.good.al) `` with your actual slug.
One or both samples are optional for an individual article; every review
domain must have at least one complete good/bad pair for evaluation. Samples
are self-contained demonstrations, not copied Base Application source and
not a deployable or compiled application.

## Community integrations

External runners and integrations can be proposed for listing under
[Community integrations](README.md#community-integrations) by pull request
under these rules:

- Listed projects must have an open-source license, be publicly readable, and
  consume BCQuality's public contracts without modifying BCQuality or implying
  official endorsement.
- BCQuality and Microsoft do not audit, test, support, or endorse external
  integrations; users are responsible for reviewing external runner code and
  secrets/permissions handling before running them.
- Maintainers may remove stale, broken, unmaintained, or out-of-scope links at
  any time.
- Once more than a few integrations exist, listings will move out of
  `docs/README.md` to a dedicated page or GitHub Discussions.

## Before opening a PR

From your BCQuality checkout, use the existing validators. The Python
validator needs Python and PyYAML; the fixture harness needs PowerShell 7.5 or later
so findings-report parsing preserves timestamp-shaped JSON strings verbatim.
If PyYAML is not installed in your development environment, install it with
`python -m pip install pyyaml`.

```powershell
python .github\scripts\validate_frontmatter.py --root .
pwsh .\tools\Test-ReviewFixtures.ps1 -Root .
pwsh .\tools\Test-ReviewContract.ps1 -Root .

$head = git rev-parse HEAD
$base = git merge-base origin/main $head
& .\.github\scripts\Get-ReviewChangedPaths.ps1 -EventName push `
    -CommitSha $head -BaseSha $base -OutputPath "$env:TEMP\changed-paths.txt"
pwsh .\tools\Test-ReviewFixtures.ps1 -Root . `
    -ChangedPathsFile "$env:TEMP\changed-paths.txt"
pwsh .\tools\Test-ReviewFixtureContexts.ps1 -Root .
```

The first command checks schema, sections, naming, sample references, and
skill registration. The second checks that every review leaf has a valid
positive/clean sample pair. The third checks the cross-surface findings-report
contract and its bounded range-normalization cases. None proves a model will
find every defect. See [evaluation](../evaluation/README.md) for optional
model-based scoring.

Run changed-path checks after committing your contribution. Plain fixture
validation alone does not establish that your changed pair is selected.
Registration-only changes are covered too. CI uses the checked-out two-parent
PR test merge and its actual first parent; the command above uses your committed
branch delta. Keep existing selection order and scope wording; wrap long routing
enumerations one item per source line rather than rewriting unrelated cues.

In the PR description, explain the mistake being prevented, supporting
evidence, applicable BC versions, and why the chosen domain owns it. For a
false positive, include the valid pattern and the incorrect finding being
prevented. Check that links and samples open from the rendered article.

Schema and stable protocol changes require approval from both maintainers.
Avoid repeating schema or contract definitions in new guides: link the
canonical READ, DO, WRITE, or Entry section instead.

## Content releases

Maintainers cut content releases on demand, roughly monthly, using the
`Release version` workflow on `main`. It tags the selected commit as
`v{major}.{minor}`. **Complete the scope and credit checks below before bumping
the manifests, and finish the checklist before cutting the tag.** The
maintainer preparing the release owns this work:

1. Verify live upstream `main`, the latest content tag, and any existing
   release-preparation PR. Compare shipped skills, routing, knowledge domains,
   and capabilities with the README and
   [coverage and limits](using-bcquality.md#coverage-and-limits). Update stale
   scope claims, distinguish broad-review composition from separately routed
   leaves, and preserve each leaf's applicability limits. Do not advertise
   unmerged pilots as shipped capabilities.
2. Refresh the [contributor snapshot](contributors.md#corrections-and-updates)
   and README spotlight together from the same exact source revision and date.
   Reconcile paginated merged PR history and first article introductions under
   the documented credit rules, including moves, restorations, and reviewed
   human coauthor exceptions. Verify totals and spotlight ordering; resolve or
   disclose ambiguous attribution rather than guessing.
3. Then set `version` in both `plugin.json` and
   `.claude-plugin/marketplace.json` to `{major}.{minor}.0`, so hosts identify
   the intended release. Align public version examples without claiming the
   proposed tag already exists. Use the preparation PR summary as the
   release-note draft, checked against the final source and previous tag.
4. Validate the final diff against current `main`: scope/routing claims,
   contributor arithmetic, matching source/date, relative links, both
   manifests and the workflow's plugin-version guard. Run applicable native
   checks and inspect the actual hosted CI results on the final source.
   Merge the preparation PR only through normal review and branch gates.
5. After that PR is merged and `main` is ready, run the existing
   [`Release version` workflow](../.github/workflows/release-version.yml) on
   `main` with the intended bump. Recheck the computed next tag and manifest
   versions first. The workflow creates the tag; it does not refresh
   documentation or contributor counts.

Use a minor bump for normal content updates and a major bump for breaking
changes. The minor is a monotonic counter: it increments across releases and
does **not** reset on a major bump. See
[updates and versions](customizing-bcquality.md#updates-and-versions) for the
separate plugin, content, and skill version identifiers.
