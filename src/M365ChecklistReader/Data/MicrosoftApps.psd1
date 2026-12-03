@{
    # Application IDs of some of Microsoft's own applications. An application ID is
    # the same in every tenant and cannot be chosen by whoever makes an application,
    # so it is safe to recognise an application by it. A display name is not: anyone
    # can give an application any name.
    #
    # The list is short on purpose. It holds the applications that are often given
    # delegated permissions in a small tenant. An application that is not here is
    # still marked as Microsoft's when Microsoft Graph says that a Microsoft tenant
    # owns it.
    Apps            = @{
        '14d82eec-204b-4c2f-b7e8-296a70dab67e' = 'Microsoft Graph Command Line Tools'
        'de8bc8b5-d9f9-48b1-a8ad-b748da725064' = 'Graph Explorer'
        '08e18876-6177-487e-b8b5-cf950c1e598c' = 'SharePoint Online Web Client Extensibility'
        '04b07795-8ddb-461a-bbee-02f9e1bf7b46' = 'Microsoft Azure CLI'
        '1950a258-227b-4e31-a9cf-717495945fc2' = 'Microsoft Azure PowerShell'
        'c44b4083-3bb0-49c1-b47d-974e53cbdf3c' = 'Azure Portal'
        'd3590ed6-52b3-4102-aeff-aad2292ab01c' = 'Microsoft Office'
        '1fec8e78-bce4-4aaf-ab1b-5451cc387264' = 'Microsoft Teams'
        'fb78d390-0c51-40cd-8e17-fdbfab77341b' = 'Microsoft Exchange REST API Based PowerShell'
        '1b730954-1685-4b74-9bfd-dac224a7b894' = 'Azure Active Directory PowerShell'
        '00000003-0000-0000-c000-000000000000' = 'Microsoft Graph'
        '00000002-0000-0000-c000-000000000000' = 'Windows Azure Active Directory'
        '00000002-0000-0ff1-ce00-000000000000' = 'Office 365 Exchange Online'
        '00000003-0000-0ff1-ce00-000000000000' = 'Office 365 SharePoint Online'
        '797f4846-ba00-4fd7-ba43-dac1f8f63013' = 'Windows Azure Service Management API'
    }

    # The application this tool signs in through when it reads Microsoft Graph.
    # Connect-MgGraph uses it when no other application is named.
    ToolSignInAppId = '14d82eec-204b-4c2f-b7e8-296a70dab67e'

    # User consent policies that Microsoft ships, and what each one allows.
    # The key is the part of the policy ID after 'ManagePermissionGrantsForSelf.'.
    ConsentPolicies = @{
        'microsoft-user-default-legacy'      = 'Users may approve any application, for any permission that does not need an administrator.'
        'microsoft-user-default-low'         = 'Users may approve applications from verified publishers, and applications registered in this tenant, for permissions classed as low impact.'
        'microsoft-user-default-recommended' = 'Microsoft manages the setting and may change what users can approve.'
        # A built-in policy that Microsoft manages. Microsoft's own pages spell its
        # ID in three ways, so all three are known here.
        'microsoft-user-default-allow-consent-apps' = 'A built-in policy that Microsoft manages. Microsoft describes it as letting users approve popular mail applications for mail permissions, under conditions that Microsoft updates.'
        'microsoft-user-allow-default-consent-apps' = 'A built-in policy that Microsoft manages. Microsoft describes it as letting users approve popular mail applications for mail permissions, under conditions that Microsoft updates.'
        'microsoft-user-default-consent-apps'       = 'A built-in policy that Microsoft manages. Microsoft describes it as letting users approve popular mail applications for mail permissions, under conditions that Microsoft updates.'
    }
}
