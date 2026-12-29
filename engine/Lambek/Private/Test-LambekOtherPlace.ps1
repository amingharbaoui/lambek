function Test-LambekOtherPlace {
    # Whether a text says its place is another one, and not which ("list the files in another folder", "in de andere
    # map"): the folder Lambek would take by itself is then the wrong one
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [string] $Text,

        [Parameter(Mandatory)]
        [string] $Language
    )

    $model = Get-LambekFormModel -Language $Language
    if (-not $model) { return $false }
    $words = $null
    foreach ($place in @(Get-LambekPlacePhrase -Read @($model.ReadText($Text)))) {
        if (@($place.Around).Count -eq 0) { continue }
        if ($null -eq $words) { $words = Get-LambekMachineWord -Language $Language }
        foreach ($word in $place.Around) {
            # ("another", "some": an indefinite word that is no article)
            if ("$($word.Feats)" -match 'PronType=Ind' -and "$($word.Feats)" -notmatch 'Definite=') { return $true }
            if ($words.Other.Contains([LambekDictionary]::Normalize("$($word.Form)")) -or $words.Other.Contains([LambekDictionary]::Normalize("$($word.Lemma)"))) { return $true }
        }
    }
    return $false
}
