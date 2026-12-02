@{
    # Delegated Microsoft Graph scopes requested at sign-in. All are read scopes.
    # A test fails if a scope here is not a read scope.
    Scopes = @(
        @{
            Scope  = 'Directory.Read.All'
            Reason = 'Read the organisation, verified domains, users, groups, app registrations, service principals and permission grants.'
            Checks = 'A1 to A4, B9 to B11, C13 to C15'
        }
        @{
            Scope  = 'Policy.Read.All'
            Reason = 'Read security defaults, Conditional Access policies, the authentication methods policy, the authorization policy, the admin consent request policy and cross-tenant partner settings.'
            Checks = 'A3 to A7, B12'
        }
        @{
            Scope  = 'RoleManagement.Read.Directory'
            Reason = 'Read admin role definitions, active role assignments and eligible role assignments.'
            Checks = 'A1 to A4'
        }
        @{
            Scope  = 'AuditLog.Read.All'
            Reason = 'Read sign-in logs, the authentication method registration report and application sign-in activity.'
            Checks = 'A6 to A8, B10'
        }
    )
}
