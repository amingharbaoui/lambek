function ConvertTo-LambekReplyPlan {
    param([string] $Text, [string] $Language, [string] $Reply, [pscustomobject] $Asked, [switch] $Spoken)

    # A plan with one step that asks for no action: the answer is the reply, or the answer to what is asked about what was told
    $step = [pscustomobject]@{
        Step = 1; Clause = $Text; Language = $Language; Status = 'Unknown'; Act = 'Question'; ActSay = $null; Statement = $null; Asked = $Asked; Confidence = 0.0; Types = ''
        Implied = @(); Guess = $null; Senses = @(); Pending = @(); FromHabit = @(); Votes = $null; Reading = $null
        Action = $null; Risk = $null; Parameters = [ordered]@{}; Questions = @(); Reads = @(); Writes = @()
        Output = $null; Script = $null; Check = $null; CardHash = $null
    }
    $plan = ConvertTo-LambekPlan -Text $Text -Steps @($step)
    $plan | Add-Member -NotePropertyName Trace -NotePropertyValue @()
    if ($Reply) { $plan | Add-Member -NotePropertyName Reply -NotePropertyValue $Reply }
    if ($Spoken) { $plan | Add-Member -NotePropertyName Spoken -NotePropertyValue $true }
    return $plan
}
