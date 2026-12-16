function Get-LambekConversationReferent {
    param([pscustomobject] $Plan)

    # The referents the plan carries from the conversation, or those of the plan alone
    if ($Plan.PSObject.Properties['Conversation'] -and $Plan.Conversation) { return @($Plan.Conversation) }
    return @(Get-LambekPlanReferent -Plan $Plan)
}
