function Split-LambekJoinedPronoun {
    # A message with the pronoun joined to its verb set apart: "copialos a D:\Archive" is "copia los a D:\Archive". Only
    # when what is left is the verb of an action, in the language of the message or of the plan it follows
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string] $Text,

        [Parameter(Mandatory)]
        [string[]] $Language
    )

    foreach ($name in @($Language | Where-Object { $_ -and $_ -ne 'auto' } | Select-Object -Unique)) {
        $joined = @(Get-LambekJoinedPronoun -Language $name)
        if ($joined.Count -eq 0) { continue }
        foreach ($match in [regex]::Matches($Text, '(?<![\p{L}\p{N}\\/._-])\p{L}{5,}(?![\p{L}\p{N}\\/._-])')) {
            $word = ConvertTo-LambekNormalizedText -Text $match.Value
            foreach ($pronoun in $joined) {
                $stem = $word.Substring(0, [math]::Max(0, $word.Length - $pronoun.Length))
                if ($stem.Length -lt 3 -or -not $word.EndsWith($pronoun)) { continue }
                $read = @((ConvertTo-LambekRequest -Text $stem -Language $name).Words)
                if ($read.Count -ne 1 -or -not (Test-LambekActionVerb -Word $read[0])) { continue }
                return [pscustomobject]@{ Text = $Text.Remove($match.Index, $match.Length).Insert($match.Index, "$stem $pronoun"); Pronoun = $pronoun; Language = $name }
            }
        }
    }
    return [pscustomobject]@{ Text = $Text; Pronoun = $null; Language = $null }
}
