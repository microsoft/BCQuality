---
bc-version: [21..]
domain: security
keywords: [inherentpermissions, indirect-permissions, attribute, least-privilege, procedure]
technologies: [al]
countries: [w1]
application-area: [all]
---

# Grant the minimum InherentPermissions a procedure needs

## Description

`[InherentPermissions(...)]` grants access for the scope of a method or event. It can only target objects in the same extension: it cannot grant access to a Base Application table from a separate extension. The attribute is available from AL runtime 9.0 (Business Central 20.0); the explicit `InherentPermissionsScope` argument used in these samples requires runtime 10.0 (Business Central 21.0).

The letters specify both the operations and the kind of access. `R` and `r` are both read-only, but `R` is direct and `r` is indirect. An indirect grant requires the object executing the operation to mediate it with a matching `Permissions` property. That property alone does not grant access to a caller who has neither a direct nor an indirect grant.

## Best Practice

Grant only the operation the procedure performs on the specific object it needs. The read-only lookup in the [`inherent-permissions-minimal-grant.good.al`](inherent-permissions-minimal-grant.good.al) grants indirect read (`'r'`) on an extension-owned setup table and pairs it with `Permissions = tabledata "Sec Sample Lookup Setup" = r` on the codeunit that reads the table. `InherentPermissionsScope::Permissions` limits the attribute to permissions rather than also granting inherent entitlements.

In the [reported Business Central 28.4 on-premises test](https://github.com/microsoft/BCQuality/issues/212), a normal session with permissions lowered through Permissions Mock could read an extension-owned table with the indirect grant and the matching property, but not with the indirect grant alone. That test did not establish behavior in real low-privileged user sessions or in Business Central online.

## Anti Pattern

The [`inherent-permissions-minimal-grant.bad.al`](inherent-permissions-minimal-grant.bad.al) grants direct read, insert, modify, and delete (`'RIMD'`) even though the lookup only reads. Reviewers should flag the extra operations and check separately whether the grant should be direct or indirect. Do not switch an indirect grant to direct just to compensate for a missing `Permissions` property.

## References

- [InherentPermissions attribute](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/attributes/devenv-inherentpermissions-attribute)
- [Permissions property](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/properties/devenv-permissions-property)
- [AL runtime versions](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/devenv-choosing-runtime)
