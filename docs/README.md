# BCQuality documentation

**New to BCQuality? Start with the [quick start](../README.md#quick-start).**
Install the plugin, discover its skills, and try an app review. No knowledge
of BCQuality's internal protocol is needed.

## Partner guides

| Goal | Guide |
| --- | --- |
| Choose direct reading, a supplied skill, or my own agent | [Ways to use BCQuality](using-bcquality.md#choose-how-to-use-bcquality) |
| Review an app, file, changes, or branch | [Using BCQuality](using-bcquality.md) |
| Support design and specification with cited knowledge | [Knowledge consultation](knowledge-consultation.md) |
| Understand a report and its limitations | [Reading your results](using-bcquality.md#reading-your-results) |
| Find a particular rule or example | [Knowledge by domain](using-bcquality.md#knowledge-by-domain) |
| Fix setup problems or report an incorrect finding | [Troubleshooting and support](troubleshooting.md) |
| Select layers, add company rules, or maintain a fork | [Customizing BCQuality](customizing-bcquality.md) |
| Add or improve shared knowledge | [Your first contribution](contributing.md#your-first-contribution) |
| Meet the people building BCQuality | [Contributors and how credit works](contributors.md) |

## Integration and technical reference

These pages are for people building integrations or maintaining skills, not
prerequisites for using the plugin.

| Reference | Purpose |
| --- | --- |
| [Minimal integration example](agent-consumption.md#try-a-minimal-integration) | A bootstrap prompt connecting your agent to a BCQuality checkout and an app folder. |
| [How agents consume BCQuality](agent-consumption.md) | Architecture, repository structure, routing, and delivery of findings. |
| [Plan guidance integration (preview)](agent-consumption.md#plan-guidance-integration-preview) | Apply BCQuality constraints to an existing development plan before implementation. |
| [Standalone runner](standalone-runner.md) | Optional model selection, scheduling, retries, and telemetry. |
| [SARIF export](standalone-runner.md#publish-findings-as-sarif) | Show accepted findings as code scanning annotations in GitHub or Azure DevOps. |
| [Global skills](../skills/README.md) | Host adapters versus internal protocol files. |
| [Knowledge-response validation](knowledge-response-validation.md) | Optional consumer checks for question fidelity and complete citation reads. |
| [Entry](../skills/entry.md) | Task context and skill dispatch. |
| [READ](../skills/read.md) | Knowledge schema, applicability, and precedence. |
| [DO](../skills/do.md) | Action-skill format and structured output contract. |
| [WRITE](../skills/write.md) | Knowledge-authoring rules. |
| [Review evaluation](../evaluation/README.md) | Sample conventions, fixture preparation, and scoring. |

### Community integrations

These are external projects maintained by community members. They are not
part of BCQuality, and neither BCQuality nor Microsoft audits, tests,
supports, or endorses them. Review external runner code and
secrets/permissions handling before running them, and report problems to the
owning project. See the
[listing policy](contributing.md#community-integrations) before proposing an
addition.

| Project | Purpose |
| --- | --- |
| [ADO-BCQuality-Linux](https://github.com/MattTraxinger/ADO-BCQuality-Linux) (external, community-maintained) | Example runner for Azure DevOps pull-request reviews on Linux agents. |
| [ADO-BCQuality-Windows](https://github.com/MattTraxinger/ADO-BCQuality-Windows) (external, community-maintained) | Example runner for Azure DevOps pull-request reviews on Windows agents. |

