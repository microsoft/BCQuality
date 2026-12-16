---
bc-version: [22..]
domain: privacy
keywords: [retention-policy, addallowedtable, addtablefiltertojsonarray, retention-policy-setup, never-delete, locked, overlapping-filters]
technologies: [al]
countries: [w1]
application-area: [all]
---

# Overlapping retention filters keep the longest applicable period

## Description

When multiple enabled lines of a standard Business Central retention policy match the same record, the longest applicable retention period wins. A matching `Never Delete` line can therefore keep a record indefinitely even when a shorter line is locked. The standard filtering implementation marks expired candidates and then removes records that another matching line still protects.

## Best Practice

For an enabled policy using line filters, compare all enabled filters for the same table. When they use the same date field, evaluate each intersection against the intended retention period. Locking a line restricts editing and enables it. It gives the line no priority over other matching periods.

For example, to keep pending portal entries indefinitely and allow processed portal entries to expire after 28 days, scope `Never Delete` to pending entries. A processed entry then matches only the 28-day line. The sample builds the filters supplied at [table registration](register-owned-log-tables-for-retention-policies.md). Their effect depends on the [active policy setup](ship-a-default-retention-policy-setup.md).

See sample: [`overlapping-retention-filters-keep-the-longest-period.good.al`](overlapping-retention-filters-keep-the-longest-period.good.al).

## Anti Pattern

A broad enabled `Never Delete` filter includes records that a narrower locked line is supposed to expire. Reordering the lines or locking the shorter line leaves the overlap intact. Report a conflict only when the filters and intended expiry establish one.

Overlaps can be deliberate. A broad 28-day policy with an indefinite hold for disputed entries correctly preserves those entries. Do not flag disabled lines or infer that a record is deleted immediately when it becomes eligible. Check the actual implementation for custom filtering, and compare the applicable dates before drawing conclusions when lines use different date fields.

See sample: [`overlapping-retention-filters-keep-the-longest-period.bad.al`](overlapping-retention-filters-keep-the-longest-period.bad.al).

## References

- [Microsoft Learn — define retention policies](https://learn.microsoft.com/dynamics365/business-central/admin-data-retention-policies).
- [System Application — locked and enabled filter parameters](https://github.com/microsoft/BCApps/blob/7196ae995e036cc8a0ce6c4ec7ab5bf11754d88c/src/System%20Application/App/Retention%20Policy/src/Retention%20Policy%20Allowed%20Tables/RetenPolAllowedTables.Codeunit.al#L123-L137).
- [System Application — mark and unmark passes](https://github.com/microsoft/BCApps/blob/7196ae995e036cc8a0ce6c4ec7ab5bf11754d88c/src/System%20Application/App/Retention%20Policy/src/Apply%20Retention%20Policy/RetenPolFilteringImpl.Codeunit.al#L85-L118) and [enabled lines and unmarking](https://github.com/microsoft/BCApps/blob/7196ae995e036cc8a0ce6c4ec7ab5bf11754d88c/src/System%20Application/App/Retention%20Policy/src/Apply%20Retention%20Policy/RetenPolFilteringImpl.Codeunit.al#L234-L264).
- [System Application — Never Delete](https://github.com/microsoft/BCApps/blob/7196ae995e036cc8a0ce6c4ec7ab5bf11754d88c/src/System%20Application/App/Retention%20Policy/src/Retention%20Period/RetentionPeriodEnum.Enum.al#L16-L22).
