---
bc-version: [all]
domain: security
keywords: [changecompany, reset, company-isolation, record, cross-company, current-company]
technologies: [al]
countries: [w1]
application-area: [all]
---

# Reset keeps the company selected by ChangeCompany

## Description

On a company-specific table, `ChangeCompany` redirects subsequent reads on that record variable. `Reset()` clears filters and restores the primary key, but the variable still points to the selected company. When a customer number exists in both companies, a subsequent `Get` may succeed and return a different customer's name.

## Best Practice

Trace which company each lookup must use and who may receive the result. A service may have permission to read a partner company solely to check eligibility while its caller may receive only current-company details. Use a separate record variable for the local lookup or call `ChangeCompany()` without an argument before reading local data on the redirected variable.

Report a security finding when the returned value or side effect crosses an evidenced company boundary. Identify the intended company, the selected company and the data exposed. `ChangeCompany` respects the user's access rights. A wrong-company value alone establishes a correctness issue. Claim unauthorized disclosure only when the code or supplied context establishes the restriction on the recipient.

See sample: [`reset-keeps-the-company-selected-by-changecompany.good.al`](reset-keeps-the-company-selected-by-changecompany.good.al).

## Anti Pattern

A service checks eligibility in a partner company, calls `Reset()` and uses the same variable to return a name that the caller may receive only from the current company. The partner's name can escape even though the eligibility check was permitted.

Do not flag a reset between two intentionally remote reads or a lookup on a separate local variable. If the intended scope is unknown, do not infer a security boundary from the method sequence alone.

See sample: [`reset-keeps-the-company-selected-by-changecompany.bad.al`](reset-keeps-the-company-selected-by-changecompany.bad.al).

## References

- [Record.ChangeCompany and the current company](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/methods-auto/record/record-changecompany-method)
- [Record.Reset and its effects on the record variable](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/methods-auto/record/record-reset-method)
