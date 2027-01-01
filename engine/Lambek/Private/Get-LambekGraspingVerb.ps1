function Get-LambekGraspingVerb {
    # The verbs a language says it has understood with, as lemmas: among the words that agree ("compris", "verstanden",
    # "capito", "entendido"), those its model reads as the past of a verb
    [CmdletBinding()]
    param([Parameter(Mandatory)] [string] $Language)

    if ($null -eq $script:GraspingVerbs) { $script:GraspingVerbs = @{} }
    if (-not $script:GraspingVerbs.ContainsKey($Language)) {
        $verbs = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        $model = Get-LambekFormModel -Language $Language
        $talk = (Get-LambekLexicon -Language $Language).Talk['Okay']
        foreach ($phrase in @($(if ($model -and $talk) { $talk.Phrases }))) {
            if (@($phrase).Count -ne 1) { continue }
            $form = "$($phrase[0])"
            $tags = $null
            if (-not $model.Tags.TryGetValue($form, [ref] $tags)) { continue }
            foreach ($tag in @($tags | Where-Object { "$_" -match '^VERB\|' -and "$_|" -match '\|(VerbForm=Part|Tense=Past)\|' })) {
                [void] $verbs.Add((ConvertTo-LambekNormalizedText -Text $model.LemmaFor($form, $tag)))
            }
        }
        $script:GraspingVerbs[$Language] = $verbs
    }
    , $script:GraspingVerbs[$Language]
}
