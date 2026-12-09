---
kind: action-skill
id: al-knowledge
version: 1
title: AL knowledge consultation
description: Answer a Business Central development question with cited knowledge, without reviewing source code.
inputs: [knowledge-query]
outputs: [knowledge-response]
bc-version: [all]
technologies: [al, javascript]
countries: [w1]
application-area: [all]
---

# AL knowledge consultation

`knowledge-query` is the caller's exact question. This skill accepts optional
target context from Entry. It does not require an app, a file, or a diff.

## Source

Start from the domain directory: run `tools/Search-Knowledge.ps1 -ListDomains`
with the enabled layers and known context. It lists every domain that has
applicable or conditional articles, with counts. Choose `-Domain` values only
from that list; never guess a domain name or pass a wildcard. A domain outside
the list returns an empty page and a warning, not proof that no knowledge
exists. Then page each chosen domain's catalog with `Search-Knowledge.ps1`.
Use READ's helpers rather than reading `knowledge-index.json` directly. When
the helpers or the prepared index are unavailable, follow READ's fallback:
discover candidate article paths in `<enabled-layer>/knowledge/**/` instead.
The catalog is discovery metadata, never the article body or evidence of
applicability.

## Relevance

Apply READ's frontmatter matching rules for any known BC version, technology,
country, and application area. Exclude definite mismatches. Keep conditional
matches with their exact unknown dimensions. Interpret competing articles and
layer precedence under READ; record any displaced article in `suppressed`.

Frontmatter applicability is not question relevance. A universal country or
version filter does not make an article answer every domain question. Candidate
keyword overlap is discovery only. After reading, retain as supporting evidence
only articles that address the requested subject and its essential constraints.

## Worklist

Route before selecting. Name the concepts the question depends on (the objects,
data, behaviours, and qualities involved), and map each concept to every
domain in the directory that could plausibly hold guidance on it. A domain's
name is a coarse label: guidance often sits in a domain named after a quality
or convention (for example `style`, `ui`, `security`, `privacy`) rather than
after the business area the question mentions. For design questions, also
include the concern domains the design touches, such as security and privacy
for data and access, error handling and telemetry for failures and
diagnostics, performance for volume, upgrade and breaking changes for
evolution, and `ui` or `style` for user-facing choices and code conventions. Prefer recall when routing: a skipped domain
hides its articles completely, while an extra domain only costs catalog
pages. Do not search every domain by default.

Choose the smallest set of articles that answers the actual question. Match
the question's concepts to article descriptions, filenames, and keywords.
Open each chosen article in full, including relevant sibling samples if cited
by that article. If the question spans domains, select each necessary domain;
do not turn a narrow question into an exhaustive corpus summary. Follow READ's
[bounded retrieval workflow](../../../skills/read.md#bounded-retrieval-for-review-skills),
including all continuation pages and complete bodies. Request each new chunk
of exact paths from `Get-KnowledgeArticles.ps1` without `-Snapshot`; its
`-Snapshot` only continues that chunk with the previous article page's
`continuation.snapshot`, never a catalog page's `snapshot`. Never truncate helper
output or treat an unread body as evidence. Do not cite an article merely
because it appeared in the index.

## Action

Answer only what the read articles support. State conditions, exceptions,
unknown target dimensions, and any unresolved conflict. Cite exact article
paths in the answer and `references`; do not infer a path from a title. This
is guidance, not a code review: do not inspect source to produce defects,
invoke review action skills, emit severities, or generate a findings-report.
If no applicable article answers the question, return `no-knowledge` instead
of filling the gap from general model knowledge under BCQuality's name.

Before choosing the outcome, check whether the supporting articles answer the
bound question rather than a broader or adjacent question. Do not replace an
unsupported domain or target with general coding or localization advice merely
because some keywords overlap. If none answers the requested subject, return
`no-knowledge` with `references: []`; the answer may explain the coverage gap,
but must not append adjacent guidance with citations. Candidate reads may be
recorded separately in execution diagnostics. Use `partial` only when articles
support a genuine part of the requested question, with the uncovered part
explicitly identified; adjacent-topic advice alone is not partial coverage.
A genuine part addresses the artifact, decision, or behaviour the question asks
about. Guidance on an upstream prerequisite, data source, or platform
constraint that the question does not ask about (for example, how to expose
data, when the question asks how to design what consumes it) is adjacent, so
the outcome is `no-knowledge`.

## Output

Return one JSON value following `schemas/knowledge-response.schema.json` and
DO's knowledge-response rules. `question` preserves the caller's question.
`completed` requires an answer to the actual question and at least one fully
read, checked supporting reference. `partial`
requires a reason and only cites articles actually read; `failed` cites none.

### Before returning

Validate the draft response before returning it. Save it to a temporary file,
save the exact question to another file as UTF-8, and write a read-evidence
file for this run from the helper output:
`{"runId": "<id>", "questionSha256": "<SHA-256 of the question file's bytes>", "reads": [{"path": "<path>", "complete": true, "bytes": <bytes>, "sha256": "<sha256>"}]}`,
with one `reads` entry per article whose complete body `Get-KnowledgeArticles.ps1`
returned, copying its `path`, `bytes` and `sha256`. Then run
`python tools/validate_knowledge_response.py <draft> --root <BCQuality root> --question-file <question> --read-evidence <evidence> --run-id <the same id>`.
If it fails, correct the draft (never the evidence) and validate again; never
return a response that fails. If a retrieval call failed, retry it once with
the exact catalog path before concluding the article is unavailable. If the
validator cannot run, check the schema, the exact question, and every cited
path against complete reads by hand. Either way this check is
self-attestation; the consumer still validates the returned response.
