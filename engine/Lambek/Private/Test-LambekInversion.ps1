function Test-LambekInversion {
    # Whether a sentence asks by putting its subject after its verb, tied to it: "y a-t-il...", "qu'est-ce que j'ai...",
    # "mon chat est-il noir". Read with the model of the language, never with a list of its words: a finite verb, and
    # after it a pronoun the model reads only as a subject ("il", "tu", "ce"), never one that can also be an object
    # ("nous", "lui", "moi"): "dis-moi", "donnez-nous", "allez-y" ask nothing
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Request
    )

    $forms = Get-LambekFormModel -Language $Request.Language
    if (-not $forms) { return $false }
    foreach ($joined in @([regex]::Matches("$($Request.Original)".ToLowerInvariant(), '\p{L}+(?:-\p{L}+)+') | ForEach-Object Value)) {
        $parts = $joined -split '-'
        $verb = @($forms.Tags[$parts[0]])
        $after = @($forms.Tags[$parts[-1]])
        $finite = @($verb | Where-Object { "|$_|" -match '^\|(VERB|AUX)\|' -and "|$_|" -match '\|VerbForm=Fin\|' -and "|$_|" -match '\|Mood=Ind\|' }).Count -gt 0
        $subject = @($after | Where-Object { "|$_|" -match '^\|PRON\|' -and "|$_|" -match '\|(Case=Nom|PronType=Dem)\|' }).Count -gt 0
        $object = @($after | Where-Object { "|$_|" -match '\|Case=(Acc|Dat)\|' }).Count -gt 0
        if ($finite -and $subject -and -not $object) { return $true }
    }
    return $false
}
