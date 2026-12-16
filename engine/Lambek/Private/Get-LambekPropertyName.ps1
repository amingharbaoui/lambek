function Get-LambekPropertyName {
    # The names Wikidata gives the properties Lambek read (Data/Knowledge/wikidata.properties.tsv, written by
    # tools/Get-LambekFacts.ps1): for each language, each name as words are compared (no accents, no case), with the
    # property it names and whether it is its label. Read once; nothing when the file is not there
    param([string] $Language)
    if ($null -eq $script:PropertyNames) {
        $script:PropertyNames = @{}
        $path = Join-Path $PSScriptRoot '../Data/Knowledge/wikidata.properties.tsv'
        if (Test-Path -LiteralPath $path -PathType Leaf) {
            $small = @{}
            foreach ($line in [IO.File]::ReadAllLines($path)) {
                if (-not $line -or $line.StartsWith('#')) { continue }
                $parts = $line -split "`t"
                if ($parts.Count -lt 4) { continue }
                $plain = [LambekFacts]::Plain($parts[3])
                # (a name of three letters or more that is no small word of the language: "in", "by", "con", "avec"
                # are other names of properties too, and name nothing in a question)
                if (-not $plain -or $plain.Length -lt 3) { continue }
                # (the names of a country's own way of the language are the language's: "pt-br" is "pt")
                $parts[1] = ($parts[1] -split '-')[0]
                if ($parts[1] -notin @(Get-LambekAvailableLanguage)) { continue }
                if (-not $small.ContainsKey($parts[1])) { $small[$parts[1]] = Get-LambekLexicon -Language $parts[1] }
                $words = $small[$parts[1]]
                if ($words -and @($plain -split ' ' | Where-Object { -not ($words.StopWords.Contains($_) -or $words.GrammarWords.Contains($_)) }).Count -eq 0) { continue }
                if (-not $script:PropertyNames.ContainsKey($parts[1])) { $script:PropertyNames[$parts[1]] = [System.Collections.Generic.List[object]]::new() }
                $script:PropertyNames[$parts[1]].Add([pscustomobject]@{ Property = $parts[0]; Plain = $plain; Label = $parts[2] -eq 'label'; Name = $parts[3] })
            }
        }
    }
    if ($script:PropertyNames.ContainsKey($Language)) { return $script:PropertyNames[$Language].ToArray() }
    return @()
}
