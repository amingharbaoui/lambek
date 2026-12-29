function Get-LambekMachineWord {
    # The words a language has for a computer (Nouns: the meaning of the English "computer" that is a kind of machine,
    # that machine itself, and a server), for being elsewhere (Remote: "remote"; Other: "other") and for being here (Near:
    # "local", "current", "own"), from WordNet, read in the language, with the English words several languages say as
    # they are ("der Computer"), and from the words tools/Learn-LambekPlaceWords.ps1 learned (Data/Forms/<language>.places)
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Language
    )

    if ($null -eq $script:MachineWords) { $script:MachineWords = @{} }
    if ($script:MachineWords.ContainsKey($Language)) { return $script:MachineWords[$Language] }

    $english = Get-LambekDictionary -Language en
    $own = $(if ($Language -eq 'en') { $english } else { Get-LambekDictionary -Language $Language })
    $say = {
        param([string[]] $Synsets)
        $words = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($synset in $Synsets) {
            foreach ($word in @($english.Written($synset, 'en')) + @($own.Written($synset, $Language))) {
                if ($word -and $word -notmatch '[_\s]') { [void] $words.Add([LambekDictionary]::Normalize($word)) }
            }
        }
        , $words
    }

    $kinds = @(foreach ($synset in $english.Senses('computer', 'en', 'n')) {
            foreach ($link in $english.Links($synset)) {
                if ($link -like 'hyper:*' -and @($english.Written($link.Substring(6), 'en')) -contains 'machine') { $synset; $link.Substring(6) }
            }
        })
    $nouns = & $say $kinds
    $servers = Get-LambekServerWord -Language $Language
    $nouns.UnionWith($servers)
    $remote = & $say @($english.Senses('remote', 'en', 'a'))
    $other = & $say @($english.Senses('other', 'en', 'a'))
    $near = & $say @(foreach ($word in 'local', 'current', 'own') { $english.Senses($word, 'en', 'a') })
    $path = Join-Path $PSScriptRoot "../Data/Forms/$Language.places"
    if (Test-Path -LiteralPath $path -PathType Leaf) {
        $sets = @{ remote = $remote; other = $other; local = $near }
        foreach ($line in [IO.File]::ReadAllLines($path)) {
            if ($line.StartsWith('#')) { continue }
            $kind, $word, $null = $line.Split("`t")
            if ($sets.ContainsKey($kind)) { [void] $sets[$kind].Add([LambekDictionary]::Normalize($word)) }
        }
    }
    $remote.ExceptWith($near)
    $other.ExceptWith($near)
    $script:MachineWords[$Language] = [pscustomobject]@{ Nouns = $nouns; Servers = $servers; Remote = $remote; Other = $other; Near = $near }
    return $script:MachineWords[$Language]
}
