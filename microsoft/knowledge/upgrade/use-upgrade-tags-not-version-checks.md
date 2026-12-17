---
bc-version: [all]
domain: upgrade
keywords: [upgrade-tag, version-check, dataversion, has-upgrade-tag, set-upgrade-tag, control-flow, commit, transaction, retry]
technologies: [al]
countries: [w1]
application-area: [all]
---

# Control upgrade execution with upgrade tags, not version checks

## Description

An upgrade tag records completion of a migration per company or database, not progress within it. Subsequent upgrades see the tag and skip the work. Hand-rolled `if MyApp.DataVersion().Major < N then ...` chains are the wrong tool: they are version-coupled, accumulate stale branches over time, and break when a tenant skips a version.

## Best Practice

Give each independent migration its own tag. For a per-company step, exit if `HasUpgradeTag` is true. Otherwise, call `SetUpgradeTag` only after all the work succeeds. By default, keep the writes and the tag in the same [transaction](../performance/understand-implicit-transaction-boundary.md) so they commit or roll back together.

Consider intermediate commits only if the execution context permits them and partial results are safe to expose. For [checkpointed batches](../performance/avoid-commit-inside-loops.md), persist progress in the same transaction as each chunk so retries skip completed work.

Without a checkpoint, verify that the entire operation can safely repeat after any intermediate commit. Check that source values remain stable and replay cannot duplicate side effects. One idempotent assignment does not establish either condition, and even safe replay does not hide partial results.

See sample: [`use-upgrade-tags-not-version-checks.good.al`](use-upgrade-tags-not-version-checks.good.al).

## Anti Pattern

Branching on `MyApp.DataVersion().Major > N`, or chains of `< N` / `< M` to decide which upgrade step to run. Such code becomes unmaintainable after a few releases and silently does the wrong thing on tenants that skip versions.

See sample: [`use-upgrade-tags-not-version-checks.bad.al`](use-upgrade-tags-not-version-checks.bad.al).

An intervening `Commit()` in the migration or a helper is a reason to inspect retry behavior, not a defect by itself. An [ignored or rejected commit](../security/commitbehavior-attribute-scopes-explicit-commits.md) does not persist the writes. If the writes commit but the upgrade fails before the tag commits, `HasUpgradeTag` returns false on retry. Look for changes that would compound on replay: an in-place conversion from dollars to cents, for example, could multiply the same amount by 100 twice.

## See also

- `first-install-dataversion-zero-check.md` — the one situation where reading `DataVersion()` is the right call.
- `register-upgrade-tags-with-subscribers.md` — how to make a tag known to the platform.

## References

- [Using upgrade tags to control upgrade code](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/devenv-upgrading-extensions#using-upgrade-tags-to-control-upgrade-code) and [the System Application's tag insert](https://github.com/microsoft/BCApps/blob/0df5cd7b68b96380d52903cf1fa41e2e0db7aaef/src/System%20Application/App/Upgrade%20Tags/src/UpgradeTagImpl.Codeunit.al#L328-L336)
- [Database.Commit()](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/methods-auto/database/database-commit-method) and [CommitBehavior](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/attributes/devenv-commitbehavior-attribute)
