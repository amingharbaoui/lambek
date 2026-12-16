function ConvertTo-LambekGeneralFact {
    [CmdletBinding()]
    param(
        # The sentence read with the words of the dictionary: who, the verb, what, where
        [Parameter(Mandatory)]
        [pscustomobject] $Reading,

        [Parameter(Mandatory)]
        [pscustomobject] $Request
    )

    # A thing told about anything, in the same shape as a thing told about an action of a pack:
    # the verb stands where the action stood, and what goes with it where the values stood
    $when = Get-LambekSaidTime -Request $Request
    $who = 'agent(speaker)'
    if ($Reading.Agent -ne 'speaker') { $who = "agent(""$($Reading.Name)"")" }
    $roles = @($who) + @(foreach ($key in $Reading.Roles.Keys) { "$key(""$($Reading.Roles[$key])"")" })
    # What is said, with or without "not": two things told are contrary when only that differs, about the same day
    $inner = "$($Reading.Verb)($($roles -join ', '))"
    $day = Get-LambekSaidDay -Request $Request
    $negated = [bool] ($Reading.PSObject.Properties['Negated'] -and $Reading.Negated)
    $form = "told($inner"
    if ($negated) { $form = "told(not($inner)" }
    if ($when) { $form += ", time(""$when"")" }
    [pscustomobject]@{
        Action     = "verb:$($Reading.Verb)"
        Parameters = $Reading.Roles
        What       = $Reading.What
        Agent      = $Reading.Agent
        Name       = $Reading.Name
        Wish       = $false
        Time       = $when
        Day        = Get-LambekSaidDay -Request $Request
        Told       = $null
        Text       = "$($Request.Original)"
        # The words said with the pronoun replaced by the one it stands for ("elle travaille" is "ma soeur travaille")
        Said       = $(if ($Reading.PSObject.Properties['Resolved'] -and $Reading.Resolved) { Get-LambekSaidFor -Text "$($Request.Original)" -Resolved $Reading.Resolved } else { $null })
        Language   = $Request.Language
        Hash       = $null
        Negated    = $negated
        Core       = "$inner|$day"
        Form       = "$form)"
    }
}
