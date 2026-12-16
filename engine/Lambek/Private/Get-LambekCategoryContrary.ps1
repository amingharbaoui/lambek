function Get-LambekCategoryContrary {
    param([object[]] $Items, [string] $Language)

    # Two words the dictionaries say are each other's contrary (learned, Data/Forms/<language>.antonyms: Wiktionary and
    # the wordnet agreeing, each the other's only contrary): nothing is both, so told "Rex est petit", "Rex est-il
    # grand ?" is no, and told "Rex est petit" and "Rex est grand", the two cannot both be true, and it is said, with
    # the dictionaries named (four values: what is told both ways is neither yes nor no). Only for two words both said
    # in the conversation, and never when a rule told ties them ("certains petits sont grands"): a sentence comes first
    if ((Get-LambekAntonym -Language $Language).All.Count -eq 0) { return }
    $words = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    # (each word with the atom it was read as: "rapido" as "op:rapido")
    $atomOf = @{}
    $tied = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($item in $Items) {
        foreach ($side in @($(if ($item.PSObject.Properties['Subject']) { $item.Subject }), $(if ($item.PSObject.Properties['Predicate']) { $item.Predicate }))) {
            if ($side) {
                foreach ($atom in @($side.Atoms)) {
                    if (-not "$atom") { continue }
                    foreach ($one in (Get-LambekCategoryAtomPart -Atom "$atom")) {
                        $key = Get-LambekCategoryContraryKey -Atom "$one"
                        [void] $words.Add($key)
                        if (-not $atomOf.ContainsKey($key)) { $atomOf[$key] = "$one" }
                    }
                }
            }
        }
        if ($item.Kind -in 'all', 'no', 'some', 'somenot' -and $item.Subject -and $item.Predicate) {
            foreach ($a in @($item.Subject.Atoms | ForEach-Object { Get-LambekCategoryContraryKey -Atom "$_" })) { foreach ($b in @($item.Predicate.Atoms | ForEach-Object { Get-LambekCategoryContraryKey -Atom "$_" })) { [void] $tied.Add("$a`t$b"); [void] $tied.Add("$b`t$a") } }
        }
    }
    $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($word in @($words | Sort-Object -CaseSensitive)) {
        # (each contrary learned of it: "small" of "big" and of "large")
        foreach ($other in @(Get-LambekContraryOf -Word $word -Language $Language)) {
            if (-not $words.Contains($other)) { continue }
            $first, $second = @($word, $other) | Sort-Object -CaseSensitive
            if (-not $seen.Add("$first`t$second") -or $tied.Contains("$first`t$second")) { continue }
            $named = Get-LambekContrarySource -Word $first -Other $second -Language $Language
            [pscustomobject]@{
                Kind = 'no'; Quantifier = ''; Individual = $null; Verb = $false; Member = $false; Default = $false
                Subject = [pscustomobject]@{ Atoms = @($atomOf[$first]) }
                Predicate = [pscustomobject]@{ Atoms = @($atomOf[$second]) }
                Written = [pscustomobject]@{ Subject = $first; Predicate = $second; Object = '' }
                Contrary = [pscustomobject]@{ Of = $first; Other = $second; From = [pscustomobject]@{ Kind = 'dictionary'; Name = $named; Id = "$first<>$second" } }
            }
        }
    }
}
