@{
    Severity = @('Error', 'Warning')

    Rules    = @{
        # The collector passes script blocks to Invoke-CollectorStep. Parameters used
        # inside those blocks count as used.
        PSReviewUnusedParameter = @{
            CommandsToTraverse = @('Invoke-CollectorStep')
        }
    }
}
